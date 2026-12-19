# 静页阅读反汇编取证 · TOC 目录跳转专项 补证 16（第 342 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证15.md`（第 334 轮）§10「未证实」U-A..U-I（9 条）。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`。
> 符号表：`stubmap.json`（1860 条 stub→mangled 名）、`r171_fixups.pkl['fix']`（chained fixups：`('bind',ord,名)` / `('rebase',va)`）。
> 本轮脚本前缀 `r342_`，全部在 `/tmp/txtr/`。本轮**只读**，未改动任何既有文件。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| **1** | `0x10005e840` = **LPV.onNavigate 的闭包体**（U-A，闭合） | 入参 `x0` 是 `Foundation.URL`（保存在 `[x19,#0x58]`，全程用 `x20` 作 swiftself 调 URL 方法）；`x20`（进入时）是闭包捕获的 `EbookPreviewView`。流程：读 `ctx._source`（字段 3 = `State<URL?>`）→ 读 `ctx._prepared`（字段 2 = `State<PreparedEbook?>`）→ 任一为 nil 直接返回 → 用 URL API 算出 `"<source 父目录>/publication-v1/"` + `hasPrefix(source.standardizedFileURL.path)` → 取相对路径后缀，在 `ctx._prepared` 的两个集合（`+0x20` 步长 0x20；`+0x88` 步长 0x50）里查表 → 命中后写 **`_location`（State<EbookLocation> setter，两处）**、**`_ready = false`**、**`_navigationID = UUID()`**。 | §1 |
| **2** | `0x10002d448` / `0x10002d510` = `view._searchReturnWindow` 的「取-提交」协程对（U-G 闭合） | 字段 47 的类型是 **`SwiftUI.State<Optional<ReaderSearchReturnWindow>>`**（记录 `0x10097bf18`）；盒 0x110 B = `{+0x00 状态值副本(0x38)、+0x38 setter 用 self(0x38)、+0x70 getter 结果(0x30)、+0xa0 newValue(0x30)、+0x108 类型元数据}`。`0x10002d510` 把 `盒+0x70` 的值拷到 `盒+0xa0` 后调 `State.wrappedValue.setter(self=盒+0x38, md=盒+0x108)` 再 `free(盒)`。 | §2 |
| **3** | D 段三个 GOT 槽的绑定细目（U-12 / U-H 事实面闭合） | `0x100b1d958 → ('bind', 2479, '_$sytN')`、`0x100b1d700 → ('bind', 2404, '_$ss5NeverON')`、`0x100b1d708 → ('bind', 2405, '_$ss5NeverOs5ErrorsWP')`。三者**全部是 UND 导入符号**（`syms.txt` 2619：`*UND* _$sytN`），本体在 dyld shared cache（libswiftCore）内。 | §3 |
| **4** | D 段 `0x1000c8334` 的入参现场（闭合） | `100036560..570`：`x0=#0 / x1=#0 / x2=x27（alloca#2 = Optional<TaskPriority>）/ x3=0x10097c810 / x4=x22（新建 0x30 B 闭包上下文，`stp x20,x24,[x0,#0x10]` 后 `0x10002962c` 内联拷入 EbookReaderView）`；返回值（新 `Task`）经 `10003657c str x0,[x19,#0x80]` 交给 `10003658c bl 0x1009740f0` 写回 `view._saveTask`。 | §4 |
| **5** | `fraction` 的去向（闭合） | onNavigate 两条分支各构造一份 `EbookLocation`：A 路（预备书命中）`section=i, fraction=0.0, chapterFraction=nil, fragment=URL.fragment, pdfPoint=nil`；B 路（锚点表命中）`section=elem+0x18, fraction=elem+0x40(Double), fragment=elem+0x30(String), chapterFraction=nil, pdfPoint=nil`。`fraction` 落在 `EbookLocation+0x08`（`10005ef20 str d8,[x19,#0x70]`，基址 `x19+0x68`）。 | §5 |
| **6** | LPV 构造现场 7 个 `EbookPreviewView` 闭包上下文的去向（补证 14 U-8 / 补证 15 U-I，闭合） | 两个结构被填：**`LocalPublicationView`**（md `0x100082fe4` → 描述符 `0x1009d7bf0`）字段 12/16/17 ← `(0x1000c667c, ctx 0x100b22108)` / `(0x1000c288c, ctx 0x100b22130)` / `(0x1000c2890, ctx 0x100b22158)`；**`ContinuousEPUBView`**（md `0x100077fd0` → 描述符 `0x1009d7c58`）字段 8/9/13/14 ← `(0x1000c2a8c, ctx 0x100b22180)` / `(0x1000c267c, ctx 0x100b221a8)` / `(0x1000c67b0, ctx 0x100b221d0)` / `(0x1000c67dc, ctx 0x100b221f8)`。写入形态全部 `stp <fn>, <ctx>, [x8]`（`x8 = base + ldrsw(md,#0xNN)`）。 | §6 |
| **7** | `_saveTask` 下游 `0x1000ed128` / `0x1000ed234` / `0x10005b7a0`（U-E 部分闭合） | `0x1000ed128`、`0x1000ed234` 都是 **async 帧分配转发器**（`swift_task_alloc`=0x1009770c0 + `stp` 帧链 + `br x1`），不是业务体；`0x10005b7a0` 是任务体恢复点：`swift_task_dealloc` → 错误分支 `cbz x20` → `swift_errorRelease`（0x100976e14）→ 继续 `swift_task_switch`（0x100977114）。**业务保存体仍未定位**（未证实）。 | §7 |
| **8** | `ScP` 家族符号全表（U-B 加固，未闭合） | `syms.txt` 里该族仅 5 个：`$sScPMa`/`$sScPMn`（元数据访问器/元数据）、`$sScP8rawValues5UInt8Vvg`、`$sScP13userInitiatedScPvgZ`、`$sScP7utilityScPvgZ`。无 demangler 仍不能给官方全名（保持未证实）。 | §8 |

---

## 1. `0x10005e840` = `LocalPublicationView.onNavigate` 的闭包体（闭合 U-A）

### 1.1 入口跳板与入参（事实）

```
1000c288c  b  0x1000c2a94              ; LPV 三闭包中 onNavigate 的跳板（补证 13/14 已定位该槽）
1000c2a94  stp x20,x19,[sp,#-0x20]!
1000c2aa0  mov x19,x0                  ; ★ 保存闭包的第 1 实参
1000c2aa4  mov x0,#0x0
1000c2aa8  bl  0x1000b7a60             ; EbookPreviewView 元数据访问器 → EbookPreviewView md
1000c2aac  ldur x8,[x0,#-0x8]          ; md[-8] = 类型上下文描述符
1000c2ab0  ldrb w8,[x8,#0x50]          ; 描述符 +0x50：上下文内联值的偏移基
1000c2ab4  add x9,x8,#0x10
1000c2ab8  bic x8,x9,x8                ; 内联值偏移（闭包上下文 → 捕获值）
1000c2abc  add x20,x20,x8              ; ★ x20 = 上下文里内联的 EbookPreviewView 地址（swiftself）
1000c2ac0  mov x0,x19                  ; x0 = 原样透传的实参
1000c2ac4  bl  0x10005e840             ; → onNavigate 体
```

- 结论（事实）：闭包**只有 1 个实参**（x0 透传），上下文 x20 指向 `EbookPreviewView` 值；同族跳板 `0x1000c2890`（onError）走 `0x1000c2ad4` 并把 `x3=0x10005f0ac`，形态一致。
- 入参类型（事实）：`10005e86c str x0,[x19,#0x58]` 后全程当作 `Foundation.URL` 用：`10005ed24 ldr x20,[x19,#0x58] ; 10005ed28 bl 0x1009724dc ($s10Foundation3URLV8fragmentSSSgvg)`、`10005eaf0 ldr x20,[x19,#0x58] ; bl 0x100972338 (URL.standardizedFileURL)`、`10005ed28` 结果 String? 直接进 `EbookLocation.fragment`（§5）⇒ **入参 = `Foundation.URL`**，语义上是「要跳去的目标链接」。

### 1.2 两个前置守卫（事实）

```
10005e978  mov x0,#0x0
10005e97c  bl  0x1000b7a60             ; EbookPreviewView md → x25
10005e984  ldrsw x20,[x0,#0x1c]        ; 槽 3（(0x1c-0x10)/4）→ EbookPreviewView 字段 3
10005e988..998  bl 0x1000260c8(0x100b6e728, 0x10097ba18)  ; 记录 → State<Optional<URL>> md
10005e99c  add x20,x23,x20             ; x23 = 闭包上下文基址；x20 = &ctx._source
10005e9a0  mov x8,x24                  ; 结果缓冲
10005e9a4  bl  0x1009740e4             ; SwiftUI.State.wrappedValue.getter
10005e9ac  mov x0,x24 ; mov w1,#1 ; mov x2,x27 ; blr x8   ; VWT+0x30 = getEnumTagSinglePayload
10005e9bc  cmp w0,#0x1 ; b.ne 0x10005e9e0
10005e9c4..9d8  bl 0x100029a38(...) ; b 0x10005f084        ; tag==1(空) → 销毁并返回
```

- 字段 3 由 `r320_typeref.py 0x1009d7e5c` 定为 **`_source`**，类型记录 `0x10097ba18` → 类型串 `0x1009eb1a8` 解出 = `State<Optional<URL>>`（`y` + `SR2→0x100b1c068(State)` + `SR2→0x100b19458(Foundation.URL)` + `Sg` + `G`）。⇒ **`guard let source = ctx._source else { return }`**。
- 第二道：
```
10005e9fc  ldrsw x8,[x25,#0x18]        ; 槽 2 → 字段 2 `_prepared`
10005ea00  add x0,x19,#0x1c0           ; dst
10005ea04  add x1,x23,x8               ; &ctx._prepared
10005ea08  mov w2,#0x108 ; bl 0x1009768d4 (memcpy)   ; 拷 264 B = State<PreparedEbook?>(8+0x100)
10005ea10..20  bl 0x1000260c8(0x100b6fd70, 0x10097cca0) ; → State<Optional<PreparedEbook>> md
10005ea24  add x8,x19,#0x2d0 ; add x20,x19,#0x1c0 ; bl 0x1009740e4 ; 取 wrappedValue
10005ea74  add x0,x19,#0x3d0 ; bl 0x100029538         ; 该类型 getEnumTag 包装（读 [x0,#8]）
10005ea7c  cmp w0,#0x1 ; b.ne 0x10005ea98
10005ea84..94  销毁 URL 缓冲后返回
```
  ⇒ **`guard let prepared = ctx._prepared else { return }`**。记录 `0x10097cca0` 的类型串 `0x100a0736e` = `State<Optional<txt_reader.PreparedEbook>>`（`SR1→0x1009d7d9c`）。

### 1.3 URL 链路：`publication-v1` 目录与 `hasPrefix`（事实）

```
10005ea98  stp  x23,x25,[x19,#0x20]    ; 存 ctx 基址 / EbookPreviewView md
10005ea9c  mov  x8,x26                 ; 结果缓冲
10005eaa0  mov  x20,x21                ; self = _source（Optional<URL> 载荷）
10005eaa4  bl   0x100972434            ; $s10Foundation3URLV25deletingLastPathComponentACyF
10005eaa8..ec4  "publication-v1" 小串（0x7570,0x6c62,0x6369,0x7461 / 0x6f69,0x2d6e,0x3176,0xee00）
10005ead8  bl   0x1009723ec            ; URL.appendingPathComponent(_:isDirectory:)  w2=1
10005eaec  mov  x8,x26 ; ldr x20,[x19,#0x58]
10005eaf4  bl   0x100972338            ; URL.standardizedFileURL（对入参 URL）
10005eaf8  mov  x20,x26 ; bl 0x100972494 ; URL.path → x22/x23 = 入参路径
10005eb14  mov  x20,x24 ; bl 0x100972494 ; URL.path → 存 [x19,#0x1c0]，再 append "/"(0x2f)
10005eb54  bl   0x100974d80            ; String.hasPrefix（self = "<父目录>/publication-v1/"，prefix = 入参路径）
10005eb6c  tbz  w22,#0x0,0x10005ed40   ; 不匹配 → 0x10005ed40：销毁临时值后直接返回（不写任何字段）
```

- 「product-v1」常量字节：`10005eaa8..ab4` 拼 `0x74616369626c7570` = `"publicati"`，`10005eab8..ac4` 拼 `0x000...2d6e6f69` + flag `0xee` = **ASCII `"publication-v1"`（14 字符小串）**。
- `10005ed40` 分支（`hasPrefix` 为假）逐条：`bl 0x100029a38`（销毁 State 副本）→ `10005ed58 ldr x0,[x19,#0x60] ; mov x1,x27 ; blr x25`（销毁 URL 缓冲）→ `10005ed64 mov x0,x21 ; mov x1,x27 ; blr x25` → `b 0x10005f084`（尾声）⇒ **路径不匹配时零写入**。

### 1.4 后缀求值与两级查表（事实）

```
10005eb7c  bl 0x100972338 / 10005eb84 bl 0x100972494   ; 入参 URL standardizedFileURL.path → x23/x22
10005ebb0  bl 0x100974c00                              ; String.count → x24
10005ebc0  adds x0,x24,#1                              ; n+1（溢出则 10005f0a8 brk）
10005ebd0  bl 0x10001c8e8                              ; String.Index 偏移
10005ebfc  bl 0x100974b40                              ; String(_: Substring) → (x26,x24) = 相对后缀
10005ec10  ldr x8,[x19,#0x3f0] ; ldr x21,[x8,#0x10]    ; 集合 #1：count
10005ec24  mov x22,#0x0 ; add x23,x8,#0x28             ; 元素步长 0x20，比较字段在 elem+0x08（String 两字）
10005ec2c  ldp x0,x1,[x23,#-0x8] ; cmp/ccmp ; 10005ec48 bl 0x100975ea8（小串比较）
10005ec38/10005ec4c 命中 → 0x10005ed74（→ §5 A 路）
10005ec60  ldr x8,[x19,#0x458] ; cbz x8 → 0x10005ee58（无表 → 清理返回）
10005ec6c  add x25,x8,#0x20 ; 步长 0x50，每轮 0x50 B 拷到 x19+0x1c0（10005eca0..ecb8）
10005ecbc  ldr d8,[x19,#0x200]                         ; 元素 +0x40 = Double（fraction）
10005ecc0  ldp x22,x20,[x19,#0x1f0]                    ; 元素 +0x30/+0x38 = 一个 String（fragment）
10005ecc4  ldr x8,[x19,#0x1d8] ; str x8,[x19,#0x30]    ; 元素 +0x18 = Int（section）
10005ecd0..ecdc 与 suffix 比对；命中 → 0x10005ece4
```

- 集合 #1 = `prepared + 0x20`（`x19+0x3d0` 是 `Optional<PreparedEbook>` 副本的载荷基址，`+0x20` 即 `catalog` 起点附近，元素 0x20 B）；集合 #2 = `prepared + 0x88`（元素 0x50 B，含 `+0x00 String / +0x18 Int / +0x30 String / +0x40 Double`）。
- 由 `r320_typeref.py 0x1009d7d9c`：`PreparedEbook` 4 个字段 = `publication` / `state: EbookReadingState` / `document: PDFDocument?` / `catalog: Array<…?>`（`SayDIRECT@0x1009d7d58G`）。**集合 #1/#2 的字段归属未逐个定名**（只证到偏移），列入未证实 U-16-C。

### 1.5 四次 `State.wrappedValue.setter`（关键：写了哪三个字段）

| # | setter 地址 | 类型记录 → 类型 | newValue 缓冲 | swiftself | 字段 |
|---|---|---|---|---|---|
| 1 | `10005ee20` | `0x10097cd10` → `State<EbookLocation>`（`0x100a0737e` = `y SR2→0x100b18098(EbookLocation) G`） | `x19+0xb0` | `x19+0x110`（状态副本） | **`_location`**（字段 5） |
| 2 | `10005ef7c` | 同上（`x22=0x100b6fde8`, `x23=0x10097cd10`） | `x19+0x68` | `x19+0xb0` | **`_location`**（字段 5） |
| 3 | `10005efe4` | `0x10097be70` → `State<Bool>`（`0x1009eb240` = `ySbG`） | `x19+0x110`（`10005efc0 strb wzr` = false） | `x19+0x170`（`_ready` 副本） | **`_ready`**（字段 7） |
| 4 | `10005f038` | `0x10097ba20` → `State<UUID>`（`0x100a5d358` = `y SR2→0x100b19738(UUID) G`） | `x27`（UUID() 缓冲） | `x24+x20` = **ctx + `ldrsw(md,#0x20)`** 直指上下文字段 | **`_navigationID`**（字段 4） |

- setter 1 现场原文：
```
10005ee10  bl  0x1000260c8            ; → State<EbookLocation> md
10005ee14  mov x1,x0                  ; x1 = md
10005ee18  add x0,x19,#0xb0           ; x0 = newValue
10005ee1c  add x20,x19,#0x110         ; x20 = swiftself（State 值副本）
10005ee20  bl  0x1009740f0            ; SwiftUI.State.wrappedValue.setter
```
- setter 3 现场原文：
```
10005efa8  ldrsw x8,[x25,#0x2c]       ; 槽 7 → 字段 7 `_ready`
10005efb0  ldrb w9,[x8] ; 10005efb4 ldr x8,[x8,#0x8]   ; 拷 8B 头 + Bool 载荷
10005efb8  strb w9,[x19,#0x170] ; 10005efbc str x8,[x19,#0x178]
10005efc0  strb wzr,[x19,#0x110]      ; newValue = false
10005efdc  add x0,x19,#0x110 ; 10005efe0 add x20,x19,#0x170 ; 10005efe4 bl 0x1009740f0
```
- setter 4 现场原文：
```
10005eff0  bl  0x100972818            ; $s10Foundation4UUIDVACycfC = UUID.init()
10005eff4  ldrsw x20,[x25,#0x20]      ; 槽 4 → 字段 4 `_navigationID`
10005f000  mov x24,x27                ; x24 = ctx 基址
10005f030  add x20,x24,x20            ; ★ swiftself 直接落在上下文里的字段
10005f034  mov x0,x27 ; 10005f038 bl 0x1009740f0
```
- 结论：**onNavigate 只写 `_location` / `_ready` / `_navigationID`**；其中 `_navigationID = UUID()` 与 `_ready = false` 在两条分支（A/B 路）汇合后的 `0x10005efa8` 段无条件执行（`10005ee54 b 0x10005efa8` 与 B 路顺序落穿均到此）；**不写 `_errorMessage`**（那是 `0x10005f0ac` onError 的活，补证 15 §4）。

### 1.6 反证/边界

- `0x10005e840` 体内**没有**对 `_prepared`/`_source`/`_errorMessage` 的 setter；`_errorMessage` 的 setter 记录（`0x10097db80` = `State<String?>`）本条函数内只出现在 `0x1000260c8` 之外——实际上**根本没出现**（`rg '0x10097db80' r342_nav.txt` 0 命中）。
- 本函数对 `x1` 只当作 `w1`（bit0）用一次（`10005ed08..` 的字符串比较路径），与 onError 的「入参是 String 两字」不同 ⇒ 三个回调用同一个跳板模板但体各不同。

---

## 2. `0x10002d448` / `0x10002d510` 的盒语义（闭合 U-G）

### 2.1 字段 47 的类型（先定名，再解盒）

```
10002d484  mov x0,#0x0
10002d488  bl  0x1000a1a40            ; EbookReaderView md
10002d48c  ldrsw x8,[x0,#0xcc]        ; 槽 (0xcc-0x10)/4 = 47 → 字段 47
10002d490  add x8,x20,x8              ; x20 = 入参 swiftself = &EbookReaderView
10002d4d0..e0  bl 0x1000260c8(0x100b7d130, 0x10097bf18)
```
- 记录 `0x10097bf18` → 类型串 `0x100a5d460`：`y` `SR2→0x100b1c068(SwiftUI.State)` `SR2→0x100b18378(txt_reader.ReaderSearchReturnWindow)` `Sg` `G` ⇒ **`State<Optional<ReaderSearchReturnWindow>>`**。
- ⇒ 字段 47 `_searchReturnWindow` 的类型 = `State<ReaderSearchReturnWindow?>`；由此 `State<T>` 尺寸 0x38 ⇒ `stride(Optional<ReaderSearchReturnWindow>) = 0x30`。

### 2.2 盒 0x110 B 的偏移逐条定名（闭合 U-G）

| 偏移 | 长度 | 定名 | 依据（地址/指令） |
|---|---|---|---|
| `+0x00` | 0x38 | `State<RSRW?>` 副本 #1（`str x0,[x21]` 之外的另一份） | `10002d4b4..c0 stp x9,x10,[x19]` / `…[x19,#0x10]` / `…[x19,#0x20]` / `str x0,[x19,#0x30]` |
| `+0x38` | 0x38 | setter 用 self（`State` 值副本） | `10002d530 str q0,[x20,#0x38]!`、`10002d550 stur q1,[x19,#0x48]`、`10002d554 stp x9,x22,[x19,#0x58]`、`10002d558 str x21,[x19,#0x68]` |
| `+0x70` | 0x30 | getter 结果（`ReaderSearchReturnWindow?`） | `10002d4e8 add x8,x19,#0x70 ; bl 0x1009740e4`；`10002d538 ldr q0,[x8,#0x70]!` |
| `+0xa0` | 0x30 | setter 的 newValue（从 `+0x70` 拷来） | `10002d540 str q0,[x23,#0xa0]!` + `10002d55c ldr q0,[x19,#0x80] ; str q0,[x19,#0xb0]` + `10002d564 stp x8,x0,[x19,#0xc0]` |
| `+0xd0` | 0x38 | `State<RSRW?>` 副本 #2（提交源） | `10002d498 stp x9,x10,[x19,#0xd0]` / `…e0` / `…f0` / `str x0,[x19,#0x100]`；`10002d52c ldp q0,q1,[x19,#0xd0]` |
| `+0x108` | 8 | 类型元数据（该字段 md） | `10002d4e4 str x0,[x19,#0x108]`；`10002d548 ldp x21,x24,[x19,#0x100]` → x24 = md |
| `+0x90/+0x98` | 8+8 | 字段值里的两个引用字（供 retain/release） | `10002d544 ldp x8,x0,[x19,#0x90]` → `10002d564 stp x8,x0,[x19,#0xc0]`；`10002d58c ldr x0,[x19,#0x98] ; bl 0x100976d00` |
| `+0xf0/+0xf8` | 8+8 | 字段值里的另外两字 | `10002d54c ldp x9,x22,[x19,#0xf0]` → `10002d554 stp …, [x19,#0x58]` |

- 构造段（`0x10002d448`）逐条事实：`10002d45c mov w0,#0x110` → `10002d470 bl 0x100976d6c (swift_coroFrameAlloc, flag 0x3b36)` 或 `10002d478 bl 0x1009768a4 (malloc)`；`10002d480 str x0,[x21]` 把盒指针写回**入参槽**；`10002d494..4c0` 把字段 47 的 0x38 B 拷两份（`+0xd0` 与 `+0x00`）；`10002d4c4 bl 0x100977048 (swift_retain)`、`10002d4cc bl 0x100976d18 (swift_bridgeObjectRetain)`（对 `[x8,#0x30]` 与 `x20=[x8,#0x20]` 两个字）；`10002d4f0 bl 0x1009740e4`（getter）；返回 `x0=0x10002d510`、`x1=盒+0x70`。
- 提交段（`0x10002d510`）逐条事实：`10002d524 ldr x19,[x0]`；`10002d52c ldp q0,q1,[x19,#0xd0]` → `+0x38`；`10002d538 ldr q0,[x8,#0x70]!` → `+0xa0`；`10002d570..578` `mov x1,x24(md) ; bl 0x1009740f0`（setter，x20=盒+0x38）；`10002d580/588` 释放 `+0xf8`/`+0x100`；`10002d5c8 b 0x1009767b4 (free)`。
- **语义（有据的推断，标注）**：这是 `SwiftUI.State.wrappedValue` 的 `_modify` 协程对：`0x10002d448` 是 yield 前段（把当前 `wrappedValue` 取到 `盒+0x70` 并把指针交给调用方），`0x10002d510` 是 resume 后段（把 `盒+0x70` 的（可能被调用方改过的）值经 `盒+0xa0` 写回）。`w1` bit0 只控制对 `盒[0x98]` 多做一次 `swift_bridgeObjectRetain` 与一次 `swift_bridgeObjectRelease`（`10002d568 tbz w1,#0…` / `10002d56c bl 0x100976d18` / `10002d58c`）。

### 2.3 A 段调用现场与「x0 到底是什么」（**更正 C1**）

```
1000360b0  bl   0x10002d448           ; 入参 x0 = x19+0x310（槽）
1000360b4  mov  x28,x0                ; 0x10002d510
1000360b8  ldr  x8,[x1,#0x28]         ; ctx+0x28 = 盒[0x98]（值里的引用字）
1000360bc  cbz  x8,0x1000360f8        ; 空 → 直接 blr x28(x0=槽, w1=0)
…
1000360dc  add  x0,x19,#0x310         ; x0 = 槽
1000360e0  mov  w1,#0x0
1000360e4  blr  x28                   ; → 0x10002d510(槽, 0)
```
⇒ `0x10002d510` 的 `x0` 是**「存放盒指针的槽」**（构造段 `str x0,[x21]` 写的就是它），`ldr x19,[x0]` 才取到盒。补证 15 §5.2 记「`x0` = State 副本地址」字面不算错但语义含糊，本轮改为「盒指针槽」。

---

## 3. D 段三槽的 GOT 细目（闭合 U-12 事实面 / U-H 反面）

`r171_fixups.pkl['fix']` 原文（chained fixups，元组 `('bind', ordinal, 符号名)`）：

| GOT 槽 | 记录 | 符号 | 在二进制里的形态 |
|---|---|---|---|
| `0x100b1d958` | `('bind', 2479, '_$sytN')` | `_$sytN` | **UND**（`syms.txt:2619  *UND* _$sytN`）⇒ 定义在 libswiftCore（dyld shared cache） |
| `0x100b1d700` | `('bind', 2404, '_$ss5NeverON')` | `_$ss5NeverON` | 同上（UND） |
| `0x100b1d708` | `('bind', 2405, '_$ss5NeverOs5ErrorsWP')` | `_$ss5NeverOs5ErrorsWP` | 同上（UND） |

- 命令行证据：`python3 -c "import pickle;F=pickle.load(open('r171_fixups.pkl','rb'))['fix'];print(F[0x100b1d958],F[0x100b1d700],F[0x100b1d708])"`
- 三条都是「按名字绑定到跨 binary 符号」——与补证 15 §7.1 的「`Task<Void,Never>.cancel()` 泛型实参三件套」结论一致，且解释了**为什么本二进制里找不到它们的字节**：它们在 shared cache。⇒ 「`$sytN + 8`」的 +8 语义**不可在本二进制静态证明**（列入未证实 U-16-B）。

---

## 4. D 段 `0x1000c8334` 的入参现场（闭合）

```
10003652c  adrp x0,0x100b21000 ; add x0,x0,#0x8b0   ; 闭包上下文类元数据
100036534  add  x1,x21,x22                          ; 尺寸
100036538  orr  x2,x8,#0x7
10003653c  bl   0x100976ca0                         ; swift_allocObject → 0x30 B 上下文
100036540  mov  x22,x0
100036544  stp  x20,x24,[x0,#0x10]                  ; 捕获字 #1/#2
100036548  add  x1,x0,x21 ; mov x0,x23 ; mov x2,x26
100036554  bl   0x10002962c                         ; initializeWithTake(EbookReaderView → 上下文内联)
100036558  adrp x3,0x10097c000 ; add x3,x3,#0x810   ; ★ x3 = 0x10097c810（async 函数指针记录）
100036560  mov  x0,#0x0                             ; x0 = 0
100036564  mov  x1,#0x0                             ; x1 = 0
100036568  mov  x2,x27                              ; x2 = alloca#2（Optional<TaskPriority>）
10003656c  mov  x4,x22                              ; x4 = 新上下文
100036570  bl   0x1000c8334                         ; → swift_task_create 包装
100036574  ldr  x8,[x19]
100036578  stp  x8,x28,[x19,#0xf0]                  ; State<Task<Void,Never>?> 副本
10003657c  str  x0,[x19,#0x80]                      ; 新 Task → newValue 缓冲
100036580  add  x0,x19,#0x80
100036584  add  x20,x19,#0xf0                       ; swiftself = 状态副本
100036588  mov  x1,x25                              ; md
10003658c  bl   0x1009740f0                         ; `view._saveTask = newTask`
```
- 结论（事实）：5 个入参 = `(0, 0, alloca#2, 0x10097c810, ctx)`，与补证 15 §6 的 `0x1000c8334` 框架逐项吻合；返回值经 `0x1009740f0`（`SwiftUI.State.wrappedValue.setter`）写回 `_saveTask`。
- 小补充：`100036500..514` 先 `bl 0x100026200`（witness 表快取，`0x100b70e00` + `[0x100b1dfe0]`）得到 `x24`，再 `stp x20,x24,[x0,#0x10]` 存进上下文；即上下文 `+0x10`/`+0x18` 两字 = 该 witness 表相关的两个引用。

---

## 5. `fraction` 的去向（闭合）

### 5.1 A 路（`0x10005ed74..0x10005ee20`）

```
10005ed7c  bl   0x1009724dc         ; URL.fragment → (x0,x1) = String?
10005ed80  ldrsw x8,[x25,#0x24]     ; 槽 5 → 字段 5 `_location`
…
10005edc4  stp  xzr,xzr,[x19,#0xb8]; ★ +0x08 fraction = 0.0（两字清零），+0x10 chapterFraction 载荷 = 0
10005edc8  str  x22,[x19,#0xb0]     ; +0x00 section = x22（集合 #1 命中下标）
10005edd0  strb w8,[x19,#0xc8]      ; +0x18 tag = 1 → chapterFraction = nil
10005edd4  stp  x0,x1,[x19,#0xd0]   ; +0x20/+0x28 fragment = URL.fragment
10005edd8  stp  xzr,xzr,[x19,#0xe0]; +0x30/+0x38 pdfPoint = (0,0)
10005ede0  strb w8,[x19,#0xf0]      ; +0x40 tag = 1 → pdfPoint = nil
10005ee18..20  setter（newValue = x19+0xb0）
```

### 5.2 B 路（`0x10005eec8..0x10005ef7c`）

```
10005eed4  ldrsw x8,[x25,#0x24]     ; 槽 5 → `_location`
10005eef4  ldp q0,q4,[x8] / 10005eef8 ldr q5,[x8]   ; 把 ctx._location 的 State 值（0x50 B）拷到栈
10005ef1c  str  x9,[x19,#0x68]      ; ★ +0x00 section = x9（= 元素 +0x18）
10005ef20  str  d8,[x19,#0x70]      ; ★ +0x08 fraction = d8（= 元素 +0x40，10005ecbc ldr d8,[x19,#0x200]）
10005ef24  str  xzr,[x19,#0x78]     ; +0x10 chapterFraction 载荷 = 0
10005ef2c  strb w8,[x19,#0x80]      ; +0x18 tag = 1 → nil
10005ef30  stp  x20,x22,[x19,#0x88] ; +0x20/+0x28 fragment = (x20,x22)
10005ef34  stp  xzr,xzr,[x19,#0x98] ; +0x30/+0x38 pdfPoint = (0,0)
10005ef3c  strb w8,[x19,#0xa8]      ; +0x40 tag = 1 → nil
```

- 结论：两处构造的字段偏移与补证 15 §1.3 的 `EbookLocation` 布局表**逐字段对号**（`+0x00 Int / +0x08 Double / +0x10 payload, +0x18 tag / +0x20 String? / +0x30,+0x38 CGPoint?, +0x40 tag`）。
- 所以「`fraction` 去向」= **onNavigate 的 A 路写 0.0，B 路把锚点元素 `+0x40` 的 Double 抄进 `EbookLocation.fraction`（`+0x08`）；随后经 `State<EbookLocation>.wrappedValue.setter` 写入 `view._location`**。
- 旁证：`0x10005ee9c` 分支（B 路中「元素两串不相等」时）走 `10005eeac bl 0x100016a10` 生成 `(x20,x22)` 再汇入 `0x10005eec8`，即 fragment 由 `0x100016a10(URL.fragment, 元素字段)` 派生；该辅助函数未定名（未证实 U-16-D）。

---

## 6. LPV 构造现场 7 个闭包上下文的去向（闭合）

`0x10005c9b4` 内 8 处 `bl 0x100976ca0 (swift_allocObject)`（`r330_lpvctor.txt` 行 481/753/768/783/797/1240/1255/1269）：

**先定基址类型（两个 md）**：
- `10005cb94 bl 0x100077fd0` → `10005d3d8 ldr x26,[x19,#0x68]`：`0x100077fd0` 是 `adrp/add x1=0x100b6e230 ; x2=0x1009d7c58 ; b 0x10002aad8` 的元数据访问器 ⇒ x26 = **`ContinuousEPUBView`**（`m.qual(0x1009d7c58)`，父 `0x1009d7c50`）；`x27 = [x19,#0x60]` = 该类型的栈副本。
- `10005cb14 bl 0x100082fe4` → `10005dc50 ldr x24,[x19,#0x40]`：`0x100082fe4` 是 `x1=0x100b6e158 ; x2=0x1009d7bf0 ; b 0x10002aad8` ⇒ x24 = **`LocalPublicationView`**（`m.qual(0x1009d7be8)` 子类型）；`x21` = 该结构的栈副本。
（字段号 = `(md偏移 − 0x10)/4`。）

| allocObject 元数据 | 结果去向 | 闭包函数指针与写入槽（原文） | 落点字段 |
|---|---|---|---|
| `0x100b22220`（第 8 个，非 EbookPreviewView 族） | `10005d150..15c stp x8,x20,[x22]`，`x8=0x1000c2e3c` | `10005d150 adrp x8,0x1000c2000 ; add x8,#0xe3c` | 未定名（见 U-16-C） |
| `0x100b22180` | `10005d578 str x0,[x19,#0xc8]` | `10005d6d8 ldrsw x8,[x26,#0x30]`（=字段 8）+ `10005d6e8 ldr x9,[x19,#0xc8]` + `10005d6ec stp x10(0x1000c2a8c),x9,[x8]` | **`ContinuousEPUBView` 字段 8** |
| `0x100b221a8` | `10005d5b4 str x0,[x19,#0xd0]` | `10005d6f0 ldrsw x8,[x26,#0x34]`（=字段 9）+ `10005d700 ldr x9,[x19,#0xd0]` + `10005d704 stp x10(0x1000c267c),x9,[x8]` | **`ContinuousEPUBView` 字段 9** |
| `0x100b221d0` | `10005d5f0 mov x23,x0` | `10005d744 ldrsw x8,[x26,#0x44]`（=字段 13）+ `10005d74c..754 stp x9(0x1000c67b0),x23,[x8]` | **`ContinuousEPUBView` 字段 13** |
| `0x100b221f8` | `10005d628 mov x25,x0` | `10005d758 ldrsw x8,[x26,#0x48]`（=字段 14）+ `10005d760..768 stp x9(0x1000c67dc),x25,[x8]` | **`ContinuousEPUBView` 字段 14** |
| `0x100b22108` | `10005dd14 str x0,[x19,#0xc8]` | `10005de54..64`：`x10=0x1000c667c`、`ldr x9,[x19,#0xc8]`、槽 `[x24,#0x40]`（=字段 12）、`stp x10,x9,[x8]` | **`LocalPublicationView` 字段 12（onReady）** |
| `0x100b22130` | `10005dd50 str x0,[x19,#0xd0]` | `10005dea8..b8`：`x10=0x1000c288c`、`ldr x9,[x19,#0xd0]`、槽 `[x24,#0x50]`（=字段 16）、`stp x10,x9,[x8]` | **`LocalPublicationView` 字段 16（onNavigate）** |
| `0x100b22158` | `10005dd88 mov x23,x0` | `10005dec0..cc`：`x9=0x1000c2890`、槽 `[x24,#0x54]`（=字段 17）、`stp x9,x23,[x8]` | **`LocalPublicationView` 字段 17（onError）** |

- 写入形态都是 `stp <fn>, <ctx>, [x8]`，`x8 = base + ldrsw(md,#0xNN)`。
- 旁的槽（同段同 md）已核：`ContinuousEPUBView` 字段 10/11/12 写空闭包 `(0x100026be8, 0)`（`10005d708/71c/730`）、字段 15 = nil（`10005d76c str xzr`）、字段 16 = 0x30 字节清零（`10005d774..784`）、字段 1/2/3/4/5/6 有独立写入（`10005d3dc/664/684/4b4/4e4/50c`）；`LocalPublicationView` 字段 7/8/9/2/3/4/5/6/10/11/13/14/15 等亦有独立写入（`10005dc54/84/ac`、`10005ddbc…de40`）。
- 与补证 13/14 的对应：字段 12/16/17 = onReady/onNavigate/onError **本轮对上号**（此前是「槽 0xc8/0xd0/x23 三个 ctx」），其中字段 16 的 `0x1000c288c → 0x1000c2a94 → 0x10005e840`（§1）、字段 17 的 `0x1000c2890 → 0x1000c2ad4 → x3=0x10005f0ac`（补证 15 §4）。
- 余下 4 个（`0x100b22180/1a8/1d0/1f8`）**全部落进 `ContinuousEPUBView`（字段 8/9/13/14）** ⇒ 补证 14 U-8 的「去向未跟」闭合到「字段号+函数指针」级；只剩这些字段的**属性名**未定名（U-16-C）。

---

## 7. `_saveTask` 下游：`0x1000ed128` / `0x1000ed234` / `0x10005b7a0`（U-E 部分闭合）

```
1000ed128  orr x29,x29,#0x1000000000000000   ; async 帧标记
1000ed148  ldp w8,w0,[x1]                    ; 尾调参数（帧大小）
1000ed158  bl  0x1009770c0                   ; swift_task_alloc
1000ed160  str x0,[x22,#0x10]
1000ed164..16c  stp x22,(0x1000f6e8c),[x0]   ; 帧链首字 → 续体 0x1000f6e8c
1000ed188  br  x1                            ; 转发到真正的函数
```
- `0x1000ed128` 与 `0x1000ed234`（`1000ed1f4..` 形态同构：`ldr x8,[x22]` / `ldr x0,[x8,#0x10]` / `bl 0x1009770d8 (swift_task_dealloc)` / `br x0`）**都是 async 帧分配/释放转发器**，不是保存业务体。⇒ 补证 15 U-E 里「`0x1000ed234` 很可能是 Task.sleep」**不成立**（更正 C2）。
- `0x10005b7a0`（任务体恢复点）：
```
10005b7c4  ldr x0,[x23,#0x48] ; 10005b7d0 bl 0x1009770d8   ; swift_task_dealloc
10005b7dc  cbz x20,0x10005b808
10005b7e4  bl  0x100976e14              ; swift_errorRelease（错误路径）
10005b7ec  ldr x8,[x24,#8] ; blr x8     ; 主路径调用
10005b838  b   0x100977114              ; swift_task_switch（下一个恢复点 0x10005b83c）
10005b858  bl  0x1009750d4              ; $sScTss5NeverORszABRs_rlE11isCancelledSbvgZ（Task.isCancelled）
10005b864  bl  0x100049a6c
```
⇒ 该段是 `Task.isCancelled` + 错误释放 + 协程切换的模板；**保存业务本体（写盘/序列化）仍未定位**（未证实 U-16-A）。

---

## 8. `ScP` 家族符号全表（未闭合，仅加固）

`rg -o '\$sScP[A-Za-z0-9_]*' syms.txt | sort -u`：

```
$sScP13userInitiatedScPvgZ    ; 静态属性 userInitiated : Self
$sScP7utilityScPvgZ           ; 静态属性 utility : Self
$sScP8rawValues5UInt8Vvg      ; rawValue : Swift.UInt8 取器（RawRepresentable）
$sScPMa                       ; 元数据访问器（metadata accessor）
$sScPMn                       ; 类型元数据本身（Mn）
```
- `stubmap` 里 4 个（`0x100975068/74/80` + 缺 `ScPMa` 由 `0x10097508c` 给出：补证 15 §6 `bl 0x10097508c = $sScPMa`）。
- 结构判据（`RawRepresentable`、`rawValue: UInt8`、`userInitiated`/`utility` 静态成员、被当 `Optional` 用）**仍只唯一匹配 `_Concurrency.TaskPriority`**；但**官方 demangle 文本仍需外部工具**，本机无可用 demangler（`/usr/local/bin/swift` 在 iSH 里 `Exec format error`），U-B 保持未证实。

---

## 9. 更正

| # | 原结论（位置） | 新证据 | 改判理由 |
|---|---|---|---|
| **C1** | 补证 15 §5.2「`0x10002d510` 只吃 `x0`（State 副本地址）」 | `10002d480 str x0,[x21]`（构造段把盒指针写进入参槽）+ `10002d524 ldr x19,[x0]`（提交段从同一槽读回盒）+ A 段 `1000360dc add x0,x19,#0x310 ; 1000360e4 blr x28` | `x0` 是**「盒指针槽」**（既非 State 副本本身，也不是闭包上下文）；`x1`/`w1` bit0 = 是否多做一次 `盒[0x98]` 的 retain/release |
| **C2** | 补证 15 §8「`0x1000ed234` 很可能是 `Task.sleep`」 | `1000ed1f4..1ec`：`ldr x8,[x22]` / `ldr x0,[x8,#0x10]` / `bl 0x1009770d8`（swift_task_dealloc）/ `br x0`；`1000ed128` 同构（`swift_task_alloc` + 帧链 `0x1000f6e8c` + `br x1`） | 两者都是 async 帧分配/释放转发器（编译器生成的 `swift_task_alloc` thunk），不含 `Duration`/`sleep` 语义；`0x06F05B59D3B20000` 的归属仍在任务体 `0x10005b71c` 之外的未定位段 |
| **C3** | 补证 15 §10 U-H「`$sytN + 8` … 推测 GOT 里存的是该元数据符号地址，+8 跳过头字」 | `r171_fixups.pkl`：`0x100b1d958 = ('bind',2479,'_$sytN')`；`syms.txt:2619  *UND* _$sytN` | 该槽是**跨镜像导入绑定**，`$sytN` 的定义不在本二进制内 ⇒ +8 的语义属 libswiftCore ABI，本二进制不可静态证明（改用「未证实 U-16-B」记录） |
| **C4** | 补证 15 §1.2/§3 只给 `EbookPreviewView` 字段名（`_source` 等）未给确切类型 | `r320_typeref.py 0x1009d7e5c`：`[3] _source BIND($s7SwiftUI5StateVMn)yBIND($s10Foundation3URLVMn)SgG`；`[2] _prepared … State<PreparedEbook?>`；`[5] _location … State<EbookLocation>`、`[7] _ready … State<Bool>`、`[4] _navigationID … State<UUID>` | 与 `0x10005e840` 的 4 个 setter 类型记录（`0x10097cd10/0x10097be70/0x10097ba20`）**逐项对齐**，`_source: State<URL?>`、`_prepared: State<PreparedEbook?>` 从「名字」升级为「名字+类型」 |

| **C5** | 补证 14 §2.5/U-8「7 个同族上下文，只有 3 个被写进 LPV 的三个闭包字段（其余去向未跟）」 | §6：7 个 ctx 的实际落点是两类结构 —— 3 个进 `LocalPublicationView`（字段 12/16/17），4 个进 **`ContinuousEPUBView`（字段 8/9/13/14）**；两个结构在同一函数 `0x10005c9b4` 内被分别初始化（md `0x100082fe4`/`0x100077fd0`） | 之前的「7 个同族上下文」其实是「两个视图各自的闭包捕获上下文」混在一起数；本轮用两个 md 的 `ldrsw` 槽把 7 个拆成 3+4 |

---

## 10. 未证实 / 下一步

| # | 项 | 现状 | 下一步 |
|---|---|---|---|
| **U-16-A** | `_saveTask` 真正的保存业务体 | 只证到任务体 `0x10005b71c` → `0x1000ed234` 是帧转发器 → 恢复点 `0x10005b7a0` 是 `isCancelled`+`swift_task_switch` 模板 | 沿 `0x10005b838` 的 `swift_task_switch` 下一恢复点（`0x10005b83c` 之后的 `0x10005b884` 段）继续；或在 `0x10005b7ec ldr x8,[x24,#8] ; blr x8` 处回读 x24（VWT/闭包）来源 |
| **U-16-B** | `$sytN + 8` 的语义（原 U-H） | `$sytN` = UND 导入（libswiftCore） | 需在 macOS 侧用 `dyld_shared_cache` 转储 libswiftCore 的 `$sytN` 布局；本二进制内不可证 |
| **U-16-C** | §6 里 7 个闭包**字段的属性名**（`ContinuousEPUBView` 字段 8/9/13/14、`LocalPublicationView` 字段 12/16/17 已给字段号+fn+ctx，但 14 个名字未定） | 两个类型的字段表未跑 `r320_typeref.py`；另 `0x100b22220` 那个第 8 个上下文的落点（`stp x8,x20,[x22]`，`x22=[x19,#0xb0]` 指向的对象）未定名 | `python3 r320_typeref.py 0x1009d7c58`（ContinuousEPUBView）与 `0x1009d7bf0`（LocalPublicationView）对齐字段名；`0x1000c67b0`/`0x1000c67dc`/`0x1000c2a8c`/`0x1000c267c` dump 看各自闭包体做什么 |
| **U-16-D** | `0x100016a10` 的语义（B 路 fragment 派生） | 只知在 `0x10005eeac` 被调，输入含 `URL.fragment` 的 String 两字，输出 String 两字 | dump `0x100016a10` 全文（0x60+ 字节，含 `mov x19,#-0x2000000000000000`） |
| **U-16-E** | `ScP` 官方 demangle 文本（原 U-B） | 5 个符号已全列；判据未变 | 本机无 demangler；等 macOS 侧 `xcrun swift-demangle` |
| **U-16-F** | 本二进制 `ContextDescriptorKind` 0x11/0x12 官方名（原 U-C） | 未动 | 查 Swift 6 ABI 文档 |
| **U-16-G** | onMove 的「case → 全大写短串」switch 归属（原 U-D） | 未动 | — |
| **U-16-H** | `0x10002d510` 的 `w1` bit0 调用方能给出 1 的现场 | 只见 `1000360e0 mov w1,#0`（值恒 0，`tbz` 分支永不执行） | 扫 `bl 0x10002d510` 的全部引用（本轮未做） |

---

## 11. 本轮脚本与文件（`/tmp/txtr/`，前缀 `r342_`）

| 文件 | 作用 |
|---|---|
| `r342_ann.py` | 给 `r326_dump.py` 的输出逐行打 `stubmap.json` 符号注解（`bl/b/blr/br` 目标） |
| `r342_ty.py` | 解 Swift 类型名（mangled type name 字节流）里的 `0x01/0x02` symbolic ref（经 `r171_fixups.pkl` 折叠到描述符名） |
| `r342_nav.txt` / `r342_nav_ann.txt` | `0x10005e840..0x10005f0ac` dump（538 条，§1/§5 原文）与其注解版 |
| `r342_box.txt` | `0x10002d448..0x10002d5cc` 重 dump（§2 原文） |
| `r342_chain.txt` | `0x1000ed128..0x1000ed240` dump（§7 原文） |

复算命令（全部只读）：

```
python3 /tmp/txtr/r326_dump.py 0x10005e840 0x10005f0ac > /tmp/txtr/r342_nav.txt
python3 /tmp/txtr/r342_ann.py   /tmp/txtr/r342_nav.txt
python3 /tmp/txtr/r326_dump.py 0x10002d448 0x10002d5cc
python3 /tmp/txtr/r326_dump.py 0x100036500 0x1000365d0
python3 /tmp/txtr/r326_dump.py 0x1000ed128 0x1000ed240
python3 /tmp/txtr/r320_typeref.py 0x1009d7e5c          # EbookPreviewView 8 字段（含 _source: State<URL?>）
python3 /tmp/txtr/r342_ty.py 0x1009ea812 0x1009eb1a8 0x100a0736e 0x100a0737e 0x1009eb240 0x100a5d358 0x100a5d460
python3 -c "import pickle;F=pickle.load(open('/tmp/txtr/r171_fixups.pkl','rb'))['fix'];print(F[0x100b1d958],F[0x100b1d700],F[0x100b1d708])"
rg -o '\$sScP[A-Za-z0-9_]*' /tmp/txtr/syms.txt | sort -u
rg -n 'swift_allocObject|0x100976ca0' /tmp/txtr/r330_lpvctor.txt
```

---

## 12. 本轮统计

- **闭合 7 项**：U-A（`0x10005e840` = onNavigate 体 + 4 个 setter + 3 个字段写入）、U-G（`0x10002d448`/`0x10002d510` 盒偏移全定名、字段 47 类型 `State<ReaderSearchReturnWindow?>`）、U-12/U-H 事实面（三槽 bind 名 + UND）、`0x1000c8334` 入参现场（5 参逐个）、`fraction` 去向（A 路 0.0 / B 路 elem+0x40 → `EbookLocation+0x08`）、7 个上下文 ctx↔fn↔落点（3 个进 `LocalPublicationView` 12/16/17，4 个进 `ContinuousEPUBView` 8/9/13/14）、`_saveTask` 下游三段定性。
- **更正 5 项**（C1..C5）。
- **部分闭合 1 项**：U-16-A（业务保存体未定位）。
- **未证实**：U-16-A..U-16-H（8 条，含原 U-B/U-C/U-D/U-H 的留存）。
